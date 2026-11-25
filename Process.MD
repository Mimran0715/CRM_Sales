For this project, I started with a data quality assessment. Before working in Excel, I created and ran a simple Python script (pandas) to determine whether there were missing values or outliers. I also extracted basic statistics and unique values for each field. The report (data_quality_assessment.txt) showed that: 
- sales_pipeline had some missing values in account, close_date, and close_value (nearly 20%). 
- accounts had missing subsidary data for most entries. this may have been intentional. 
- products range in sales_price, with a min of 55 and max of 26,768. 
- accounts establishment dates vary in range from 1979 to 2017. 

I then took a look over the data in excel to understand the data model: 
- The products being sold are in 7 total types of the GTX and MG product families. 
- the sales_pipeline entries include sales_agent (sales_teams), product (products), account (accounts). these can be used as primary keys for joins. 
- additional measures can be established in sales_pipeline for close_date - engage_date + can compare with close value and deal_state.
 

In Excel, I loaded and cleaned data errors (spelling). I then developed several pivot tables in order to answer analysis questions. 